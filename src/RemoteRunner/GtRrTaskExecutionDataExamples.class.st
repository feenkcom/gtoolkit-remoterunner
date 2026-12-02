"
I show how the execution data of a task takes the data its worker sends back.
"
Class {
	#name : #GtRrTaskExecutionDataExamples,
	#superclass : #Object,
	#category : #'RemoteRunner-Examples'
}

{ #category : #examples }
GtRrTaskExecutionDataExamples >> additionalDataFromTheWorkerIsFoundBySymbolKeys [
	"The worker's additional data arrives through LeJsonV4 with String keys; the task data is read with Symbol keys (#messageTally, #logger)"

	<gtExample>
	<return: #GtRrTaskExecutionData>
	| workerData workerAdditionalData taskData |
	workerAdditionalData := GtStringContentDictionary new.
	workerAdditionalData at: 'messageTally' put: 42.
	workerData := GtRrWorkerExecutionData new.
	workerData additionalData: workerAdditionalData.
	taskData := GtRrTaskExecutionData new.
	taskData additionalDataAt: #logger put: 'a logger'.
	taskData updateFromWorker: workerData.
	self assert: (taskData additionalDataAt: #messageTally) equals: 42.
	self assert: (taskData additionalDataAt: #logger) equals: 'a logger'.
	self assert: taskData additionalData size equals: 2.
	^ taskData
]
